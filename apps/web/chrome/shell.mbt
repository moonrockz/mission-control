///|
/// The single invariant top bar of the adaptive shell.
fn shell_top_bar(
  model : Model,
  emit : @cmd.Emit[Msg],
  mac~ : Bool,
  has_navigation~ : Bool = false,
  has_inspector~ : Bool = false,
  has_project~ : Bool = false,
) -> @html.Html {
  let assigned = assign_dock_roles(
    model.panel_docks,
    has_navigation~,
    has_inspector~,
    has_project~,
  )
  let back_btn = @rui.button(
    variant=Ghost,
    size=IconSm,
    title="\{Action::NavigateBack.title()} (\{Shortcut::GoBack.text(mac~)})",
    attrs=action_attrs(NavigateBack, model)
      .aria_label(Action::NavigateBack.title())
      .aria_keyshortcuts(Shortcut::GoBack.aria(mac~)),
    on_click=emit(ActionChosen(NavigateBack)),
    @assets.decorative_icon(ChevronLeft),
  )
  let fwd_btn = @rui.button(
    variant=Ghost,
    size=IconSm,
    title="\{Action::NavigateForward.title()} (\{Shortcut::GoForward.text(mac~)})",
    attrs=action_attrs(NavigateForward, model)
      .aria_label(Action::NavigateForward.title())
      .aria_keyshortcuts(Shortcut::GoForward.aria(mac~)),
    on_click=emit(ActionChosen(NavigateForward)),
    @assets.decorative_icon(ChevronRight),
  )
  let sidebar_toggle = match (model.strip, model.primary_sidebar) {
    (Home, _) | (_, Shown) => @html.nothing
    (_, Hidden) =>
      @html.span(
        class="mc-hidden-primary-sidebar",
        primary_sidebar_button(Shown, emit, mac~),
      )
  }
  // Only Delivery has a switch: between `Build` and `Review` (design UI-3).
  let tabs = model.strip.switch_tabs()
  let perspectives = if model.shows_perspective() && !tabs.is_empty() {
    @html.div(
      class="mc-persp-switch",
      attrs=@html.Attrs::build()
        .role("tablist")
        .aria_label("\{model.strip.label()} view"),
      tabs
      .iter()
      .map(perspective => perspective_button(perspective, tabs, model, emit))
      .to_array(),
    )
  } else {
    @html.nothing
  }
  let find_btn = if model.strip is Home {
    @html.div(class="mc-home-find", palette_button(emit(PaletteOpened), mac~))
  } else {
    match model.primary_sidebar {
      Shown => @html.nothing
      Hidden =>
        @rui.button(
          variant=Ghost,
          size=Sm,
          title="Find… (\{Shortcut::OpenPalette.text(mac~)})",
          attrs=@html.Attrs::build().aria_keyshortcuts(
            Shortcut::OpenPalette.aria(mac~),
          ),
          on_click=emit(PaletteOpened),
          [@assets.decorative_icon(Search), @html.span("Find…")],
        )
    }
  }
  let appearance_glyph : @assets.Icon = match model.appearance {
    System => Monitor
    Light => Sun
    Dark => Moon
  }
  let appearance_btn = @rui.button(
    variant=Ghost,
    size=IconSm,
    title="Appearance: \{model.appearance.label()} (click for \{model.appearance.next().label()})",
    attrs=@html.Attrs::build().aria_label(
      "Cycle appearance (current: \{model.appearance.label()})",
    ),
    on_click=emit(AppearanceCycled),
    @assets.decorative_icon(appearance_glyph),
  )
  let agents_btn = @rui.button(
    id=@state.agent_drawer_toggle_id,
    variant=if model.agents.open { Secondary } else { Ghost },
    size=Sm,
    title=if model.strip is Agents {
      "Focus Sessions"
    } else if model.agents.open {
      "Close Agent Sessions"
    } else {
      "Open Agent Sessions"
    },
    attrs=action_attrs(ToggleAgentDrawer, model)
      .aria_label(
        if model.strip is Agents {
          "Focus Sessions"
        } else {
          Action::ToggleAgentDrawer.title()
        },
      )
      .aria_expanded(model.agents.open.to_string()),
    on_click=emit(ActionChosen(ToggleAgentDrawer)),
    [
      @assets.decorative_icon(Terminal),
      @html.span(class="mc-settings-label", "Agents"),
    ],
  )
  let nav_btn = if model.shows_perspective() {
    navigation_pane_button(model, emit, assigned.navigation)
  } else {
    @html.nothing
  }
  let inspector_btn = if model.shows_perspective() {
    inspector_pane_button(model, emit, assigned.inspector)
  } else {
    @html.nothing
  }
  // The control is there only when the main area has the secondary sidebar.
  let secondary_btn = if model.shows_perspective() {
    secondary_sidebar_button(model, emit, assigned.secondary)
  } else {
    @html.nothing
  }
  let crumb = match (model.strip, model.open_project()) {
    (Home, _) => @html.nothing
    (_, Some(project)) => {
      let live_grade_chip : @html.Html = if model.has_perspectives() {
        match model.active_live_sdlc() {
          Some(sdlc) if !sdlc.evaluations.is_empty() =>
            match sdlc.rollup_outcome {
              Scored(score~, grade~) =>
                @html.span(
                  class=live_grade_class(grade.to_string()),
                  title="Workspace rollup scorecard: Grade \{grade} (\{@state.format_shown_score(score)}/100)",
                  grade.to_string(),
                )
              Unscored =>
                @html.span(
                  class="mc-pill-muted",
                  title="Workspace rollup scorecard: No score",
                  "No score",
                )
            }
          _ => @html.nothing
        }
      } else {
        @html.nothing
      }
      let title_text = if project.demo {
        "Local demo · " + project.title.to_string()
      } else {
        project.title.to_string()
      }
      let workspace_chip = match model.active_workspace_value() {
        Some(active_ws) => workspace_pill(active_ws)
        None => @html.nothing
      }
      @rui.button(
        variant=Ghost,
        size=Sm,
        title="Switch project or workspace (\{Shortcut::OpenPalette.text(mac~)})",
        attrs=@html.Attrs::build().aria_label(
          "Switch project or workspace \{title_text}",
        ),
        on_click=emit(PaletteOpened),
        style=[
          "display:flex;flex:0 1 auto;flex-shrink:1;align-items:center;gap:0.45rem;min-width:0;max-width:100%;overflow:hidden;padding-inline:0.45rem",
        ],
        [
          @html.span(
            class="mc-cut",
            style=[
              "flex:0 1 auto;min-width:0;font-size:0.8125rem;font-weight:600;color:var(--rui-foreground)",
            ],
            title_text,
          ),
          workspace_chip,
          live_grade_chip,
        ],
      )
    }
    (_, None) => @html.nothing
  }
  @html.header(
    class=if model.strip is Home {
      "mc-shell-bar mc-home-bar"
    } else {
      "mc-shell-bar"
    },
    [
      @html.strong(
        class="mc-zen-title mc-cut",
        if model.shows_perspective() {
          if model.perspective is Knowledge {
            model.knowledge_view.label()
          } else {
            model.perspective.label()
          }
        } else {
          model.strip.label()
        },
      ),
      @html.div(class="mc-shell-bar-left", [
        if model.strip is Home {
          brand_header_button(model, on_click=emit(OpenSettingsTab(Appearance)))
        } else {
          sidebar_toggle
        },
        nav_btn,
        back_btn,
        fwd_btn,
        crumb,
      ]),
      @html.div(class="mc-shell-bar-persp", perspectives),
      @html.div(class="mc-shell-bar-right", [
        if model.can_read() {
          @html.button(
            id="mc-enter-reading",
            class="mc-layout-button",
            attrs=@html.Attrs::build().aria_label("Reading"),
            title="Reading",
            on_click=emit(FocusChanged(EnterReading)),
            [@assets.decorative_icon(BookOpen), @html.span("Reading")],
          )
        } else {
          @html.nothing
        },
        @html.button(
          id="mc-zen",
          class="mc-layout-button",
          title=if model.focus_mode is Work(Zen) { "Exit Zen" } else { "Zen" },
          attrs=@html.Attrs::build().aria_label(
            if model.focus_mode is Work(Zen) {
              "Exit Zen"
            } else {
              "Zen"
            },
          ),
          on_click=emit(
            FocusChanged(
              if model.focus_mode is Work(Zen) {
                Leave
              } else {
                EnterZen
              },
            ),
          ),
          [
            @assets.decorative_icon(
              if model.focus_mode is Work(Zen) {
                Minimize
              } else {
                Maximize
              },
            ),
            @html.span(
              if model.focus_mode is Work(Zen) {
                "Exit Zen"
              } else {
                "Zen"
              },
            ),
          ],
        ),
        if model.demo_project() is None &&
          model.feedback_return is Some(link) &&
          Some(link.target) == model.open_id() {
          @rui.button(
            variant=Outline,
            on_click=emit(Improvements(OpenFeedback(link.source, link.outcome))),
            "Return to feedback",
          )
        } else {
          @html.nothing
        },
        if Action::CaptureFeedback.enabled(model) {
          @html.button(
            id="capture-feedback",
            class="mc-layout-button",
            title="Add feedback",
            attrs=@html.Attrs::build().aria_label("Add feedback"),
            on_click=emit(ActionChosen(CaptureFeedback)),
            [@assets.decorative_icon(MessageSquare)],
          )
        } else {
          @html.nothing
        },
        find_btn,
        agents_btn,
        appearance_btn,
        inspector_btn,
        secondary_btn,
      ]),
    ],
  )
}

///|
/// The pill with the line or the revision of a workspace.
fn workspace_pill(workspace : @app.Workspace) -> @html.Html {
  let glyph_class = match workspace.position {
    OnLine(..) | Unborn(..) => "mc-tree-glyph mc-glyph-branch"
    Detached(..) => "mc-tree-glyph mc-glyph-warn"
    Unversioned => "mc-tree-glyph"
  }
  @html.span(
    class="mc-ws-pill",
    title="Active workspace: \{workspace.name} — \{workspace.path}",
    [
      @html.span(
        class=glyph_class,
        @assets.position_icon(workspace.position, size=Sm),
      ),
      @html.span(class="mc-cut", workspace_primary_label(workspace)),
    ],
  )
}

///|
/// The control that collapses and expands the project header. It has the same element
/// in the two states, so it keeps the focus.
fn project_header_button(
  shown : ProjectHeader,
  model : Model,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let action = Action::SetProjectHeader(shown.other())
  @html.button(
    id=project_header_control_id,
    class="mc-pane-toggle-btn",
    type_="button",
    title=action.title(),
    attrs=action_attrs(action, model)
      .aria_label(action.title())
      .aria_expanded((shown is HeaderExpanded).to_string())
      .aria_controls(project_header_details_id),
    on_click=emit(ActionChosen(action)),
    @assets.decorative_icon(
      match shown {
        HeaderExpanded => ChevronUp
        HeaderCollapsed => ChevronDown
      },
    ),
  )
}

///|
/// The header between the top bar and the perspective. Its first line has the gate
/// chips (grade with score, workflow, floor) and the view control, at the same place in
/// the two states. `HeaderExpanded` adds the name, and a second line with the
/// repository and the path. `HeaderCollapsed` shows the first line only. The top bar
/// always has the name, the workspace and the grade, so the header does not show the
/// workspace again.
fn project_header(
  project : @app.Project,
  model : Model,
  emit : @cmd.Emit[Msg],
  perspective_toggle~ : @html.Html,
) -> @html.Html {
  let active_ws = model.active_workspace_value()
  let shown = model.shown_project_header()
  let collapsed = shown is HeaderCollapsed
  let title = if collapsed {
    // The title stays for assistive technology and for the focus.
    @html.h1(
      id=main_title_id,
      class="mc-sr-only",
      attrs=@html.Attrs::build().tabindex(-1),
      project.title.to_string(),
    )
  } else {
    main_title(project.title.to_string())
  }
  let chips : Array[@html.Html] = []
  if model.active_live_sdlc() is Some(sdlc) {
    if !sdlc.evaluations.is_empty() {
      chips.push(
        match sdlc.rollup_outcome {
          Scored(score~, grade~) =>
            @html.span(
              class=live_grade_class(grade.to_string()),
              title="Workspace rollup scorecard",
              "Grade \{grade} · \{@state.format_shown_score(score)}",
            )
          Unscored =>
            @html.span(
              class="mc-pill-muted",
              title="Workspace rollup scorecard",
              "No score",
            )
        },
      )
    }
    // The title and the score floor of the effective workflow: the floor is
    // the value that the gates use.
    let workflow = sdlc.effective_workflow
    chips.push(
      if model.perspective is Plan {
        workflow_link(workflow.title, emit)
      } else {
        @html.span(
          class="mc-pill-brand",
          title="Workflow \{workflow.name}",
          workflow.title,
        )
      },
    )
    chips.push(
      @html.span(
        class="mc-pill-warn",
        "Floor >= \{sdlc.effective_workflow.score_floor.value.to_int()}",
      ),
    )
  } else if model.perspective is Plan &&
    model.active_workspace_value() is Some(_) {
    chips.push(workflow_link("Workflow", emit))
  }
  // The collapsed header keeps the element, so that the control always has a target.
  let details : Array[(String, @html.Html)] = []
  if !collapsed {
    let display_path = match active_ws {
      Some(live) => live.path
      None => project.path
    }
    let effective_folder = match active_ws {
      Some(live) => live.folder
      None => project.folder
    }
    if effective_folder is Missing {
      details.push(
        (
          "folder-warning",
          @html.p(class="mc-warning mc-project-strip-warning", [
            @html.span(style=["font-weight:600"], folder_not_found),
            @html.span(
              ". Put the folder back at this path, or remove the project from the list.",
            ),
          ]),
        ),
      )
    }
    // The repository and the path are in one line, which wraps in a narrow window.
    details.push(
      (
        "meta",
        @html.div(class="mc-project-strip-meta", [
          match project.caption {
            Some(caption) => @html.span(caption.to_string())
            None => @html.nothing
          },
          @html.span(class="mc-project-strip-path", display_path),
        ]),
      ),
    )
  }
  let controls : Array[(String, @html.Html)] = [
    ("view-toggle", perspective_toggle),
  ]
  if model.perspective is Plan && !project.demo {
    let id = "mc-project-setup"
    controls.push(
      (
        "setup",
        @rui.button(
          variant=Outline,
          size=Sm,
          attrs=@html.Attrs::build().id(id).aria_describedby(main_title_id),
          disabled=!(model.connection is Connected) || model.home_scope_locked(),
          on_click=emit(
            RepositoryChanged(
              Begin(Registered(project.id, model.active_workspace_id()), id),
            ),
          ),
          [
            @assets.decorative_icon(Settings, size=Sm),
            @html.text("Set up project"),
          ],
        ),
      ),
    )
  }
  // The control is there only when the user can use it.
  if model.can_change_project_header() {
    controls.push(
      (
        Action::SetProjectHeader(shown).id().key(),
        project_header_button(shown, model, emit),
      ),
    )
  }
  @html.div(
    class=if collapsed {
      "mc-project-strip collapsed"
    } else {
      "mc-project-strip"
    },
    [
      @html.div(class="mc-project-strip-chips", [title, ..chips]),
      @html.div(class="mc-project-strip-controls", Map(controls)),
      @html.div(
        id=project_header_details_id,
        class="mc-project-strip-details",
        Map(details),
      ),
    ],
  )
}

///|
fn perspective_button(
  perspective : Perspective,
  tabs : ReadOnlyArray[Perspective],
  model : Model,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let action = Action::SetPerspective(perspective)
  let active = model.perspective == perspective
  @html.button(
    id=perspective.tab_id(),
    class=if active { "mc-persp-btn active" } else { "mc-persp-btn" },
    attrs=action_attrs(action, model)
      .role("tab")
      .aria_selected(active.to_string())
      .aria_controls(perspective_panel_id)
      .tabindex(if active { 0 } else { -1 })
      .aria_label(action.title())
      .on_keydown(event => {
        guard !event.is_composing() &&
          !event.ctrl_key() &&
          !event.alt_key() &&
          !event.meta_key() &&
          !event.shift_key() else {
          @cmd.none
        }
        match perspective.move_tab(event.key(), tabs) {
          Some(next) => {
            event.prevent_default()
            emit(PerspectiveTabMoved(next))
          }
          None => @cmd.none
        }
      }),
    on_click=emit(ActionChosen(action)),
    @html.span(perspective.label()),
  )
}

///|
/// Plain-English description of why a repository store is unavailable.
fn unavailable_reason_label(reason : @app.UnavailableReason) -> String {
  match reason {
    StoreMissing => "The repository store was not found on disk."
    BackendNotKnown(backend) =>
      "This build does not know the workspace backend '\{backend}'."
    ToolMissing => "The required VCS tool is not installed or not on PATH."
    TimedOut => "Inspecting the repository timed out."
    Failed(message) => message
  }
}

///|
/// Guided state shown when a repository project has zero attached workspaces (`Empty`).
fn empty_workspace_view(
  project : @app.Project,
  model : Model,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let remove = Action::RemoveProject(project)
  let add = if project.backend == @app.BackendId::git() {
    Action::AddWorkspaceAction(project)
  } else {
    Action::AddProject
  }
  let command_hint = if project.backend == @app.BackendId::git() {
    "mission-control workspace add \{project.id.short_id()} <path>"
  } else {
    "Attach a checkout to this repository."
  }
  @html.div(
    style=[
      "flex:1;min-height:0;overflow:auto;padding:2rem 1.5rem;display:flex;justify-content:center;align-items:flex-start",
    ],
    [
      @html.div(
        class="mc-surface-card",
        style=[
          "max-width:36rem;width:100%;padding:1.5rem;display:flex;flex-direction:column;gap:0.875rem",
        ],
        [
          main_title(project.title.to_string()),
          @html.p(
            style=[text_style, "font-family:var(--mc-mono);font-size:0.75rem"],
            project.path,
          ),
          @html.p(
            style=[text_style],
            "This repository has no attached workspaces yet. Add an existing checkout folder or create a new Git worktree to open Plan, Build, Review, and Knowledge perspectives.",
          ),
          code_viewer(
            command_hint,
            lang=Shell,
            label="Add an existing checkout",
            copy_id="mc-copy-worktree-cmd",
            word_wrap=model.word_wrap,
            on_toggle_wrap=emit(WordWrapToggled),
            emit,
            compact=true,
          ),
          @html.div(style=["display:flex;gap:0.5rem;flex-wrap:wrap"], [
            @rui.button(
              size=Sm,
              attrs=action_attrs(add, model),
              on_click=emit(ActionChosen(add)),
              add.title(),
            ),
            @rui.button(
              variant=Outline,
              size=Sm,
              attrs=action_attrs(remove, model),
              on_click=emit(ActionChosen(remove)),
              remove.title(),
            ),
          ]),
        ],
      ),
    ],
  )
}

///|
/// Guided state shown when a repository store is unavailable (`Unavailable`).
fn unavailable_workspace_view(
  project : @app.Project,
  reason : @app.UnavailableReason,
  remembered : ReadOnlyArray[@app.RememberedWorkspace],
  model : Model,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let remove = Action::RemoveProject(project)
  let remembered_list = if remembered.is_empty() {
    @html.nothing
  } else {
    @html.div(style=["display:flex;flex-direction:column;gap:0.375rem"], [
      @html.span(class="mc-kicker", "Remembered workspaces"),
      @html.fragment(
        remembered
        .iter()
        .map(ws => {
          @html.div(
            style=[
              "display:flex;flex-direction:column;gap:0.125rem;padding:0.5rem 0.625rem;border:1px solid var(--rui-border);border-radius:0.45rem",
            ],
            [
              @html.strong(style=["font-size:0.8125rem"], ws.name.to_string()),
              @html.span(
                style=[
                  "font-family:var(--mc-mono);font-size:0.75rem;color:var(--rui-muted-foreground)",
                ],
                ws.path,
              ),
            ],
          )
        })
        .to_array(),
      ),
    ])
  }
  @html.div(
    style=[
      "flex:1;min-height:0;overflow:auto;padding:2rem 1.5rem;display:flex;justify-content:center;align-items:flex-start",
    ],
    [
      @html.div(
        class="mc-surface-card",
        style=[
          "max-width:36rem;width:100%;padding:1.5rem;display:flex;flex-direction:column;gap:0.875rem",
        ],
        [
          main_title(project.title.to_string()),
          @html.p(
            class="mc-warning",
            style=["margin:0;font-size:0.875rem;font-weight:600"],
            "Workspaces unavailable",
          ),
          @html.p(style=[text_style], unavailable_reason_label(reason)),
          @html.p(
            style=[text_style, "font-family:var(--mc-mono);font-size:0.75rem"],
            project.path,
          ),
          remembered_list,
          @html.div(style=["display:flex;gap:0.5rem;flex-wrap:wrap"], [
            @rui.button(
              variant=Outline,
              size=Sm,
              attrs=action_attrs(remove, model),
              on_click=emit(ActionChosen(remove)),
              remove.title(),
            ),
          ]),
        ],
      ),
    ],
  )
}

///|
/// The adaptive shell canvas for an open live `@app.Project`.
fn shell_project_view(
  project : @app.Project,
  model : Model,
  emit : @cmd.Emit[Msg],
  perspective_toggle~ : @html.Html,
  perspective_view~ : PerspectiveView,
) -> @html.Html {
  match model.open_workspaces() {
    Some(Ready(Empty)) =>
      if model.main_surface is ConfigEditorSurface(_) {
        return config_editor_canvas(model, emit)
      } else {
        return empty_workspace_view(project, model, emit)
      }
    Some(Ready(Unavailable(reason~, remembered~))) =>
      if model.main_surface is ConfigEditorSurface(_) {
        return config_editor_canvas(model, emit)
      } else {
        return unavailable_workspace_view(
          project, reason, remembered, model, emit,
        )
      }
    Some(Failed(message)) =>
      if model.main_surface is ConfigEditorSurface(_) {
        return config_editor_canvas(model, emit)
      } else {
        return unavailable_workspace_view(
          project,
          Failed(message),
          [],
          model,
          emit,
        )
      }
    None | Some(Loading) | Some(Ready(Populated(_))) => ()
  }
  let ws = model.active_mockup()
  let project_strip = project_header(project, model, emit, perspective_toggle~)
  let (inspector, inspector_open) : (@html.Html, Bool) = if model.perspective !=
    Review &&
    model.perspective != Knowledge {
    match (model.live_inspector_item_id(), model.active_live_intent()) {
      (Some(item_id), Some(intent)) if intent.items
        .iter()
        .any(item => item.id == item_id) =>
        (live_change_inspector(model, intent, item_id, emit), true)
      _ =>
        if ws.inspector_open() {
          (floating_inspector(model, ws, emit), true)
        } else {
          (@html.nothing, false)
        }
    }
  } else {
    (@html.nothing, false)
  }
  let stage_cls = if inspector_open && model.inspector_dock is Pinned {
    "mc-perspective-stage inspector-pinned"
  } else {
    "mc-perspective-stage"
  }
  let center_children : Array[(String, @html.Html)] = match model.main_surface {
    ResolvingDocument(_, _) =>
      [("resolving-document", @html.p("Opening document…"))]
    WorkspaceSource(req, reply) =>
      [("workspace-source", workspace_source_canvas(model, emit, req, reply))]
    ConfigEditorSurface(_) =>
      [("config-editor", config_editor_canvas(model, emit))]
    PerspectiveSurface =>
      [
        ("perspective-canvas", perspective_view.canvas),
        ("perspective-inspector", inspector),
      ]
  }
  let stage = @html.div(
    id=perspective_panel_id,
    class=stage_cls,
    // The tab of the switch labels the panel in Delivery, and the strip item labels
    // it in the other items, so the label always names an element of the page.
    attrs=if model.strip.switch_tabs().is_empty() {
      @html.Attrs::build()
      .role("region")
      .aria_labelledby(model.strip.button_id())
    } else {
      @html.Attrs::build()
      .role("tabpanel")
      .aria_labelledby(model.perspective.tab_id())
    },
    Map(center_children),
  )
  let project_panel = Some(project_dock_panel(project, model))
  let nav_panels = panels_for_slot(
    Navigation,
    model,
    perspective_view.navigation,
    perspective_view.inspector,
    project_panel,
  )
  let insp_panels = panels_for_slot(
    Inspector,
    model,
    perspective_view.navigation,
    perspective_view.inspector,
    project_panel,
  )
  let sec_panels = panels_for_slot(
    Secondary,
    model,
    perspective_view.navigation,
    perspective_view.inspector,
    project_panel,
  )
  let workbench_children : Array[(String, @html.Html)] = []
  append_dock_slot(workbench_children, Navigation, nav_panels, model, emit)
  workbench_children.push(("stage", stage))
  append_dock_slot(workbench_children, Inspector, insp_panels, model, emit)
  append_dock_slot(workbench_children, Secondary, sec_panels, model, emit)
  @html.div(
    style=[
      "display:flex;flex-direction:column;flex:1;min-width:0;min-height:0;overflow:hidden",
    ],
    [
      project_strip,
      @html.div(
        class="mc-shell-workbench",
        attrs=@html.Attrs::build()
          .data_set("nav-slot", model.panel_docks.navigation.wire_name())
          .data_set("inspector-slot", model.panel_docks.inspector.wire_name())
          .data_set("project-slot", model.panel_docks.project.wire_name()),
        Map(workbench_children),
      ),
    ],
  )
}

///|
fn inspector_pin_button(pinned : Bool, emit : @cmd.Emit[Msg]) -> @html.Html {
  let label = if pinned {
    "Unpin inspector to floating sheet"
  } else {
    "Pin inspector to sidebar"
  }
  @rui.button(
    id="mc-inspector-pin",
    variant=Ghost,
    size=IconSm,
    class=if pinned {
      "mc-inspector-pin-btn active"
    } else {
      "mc-inspector-pin-btn"
    },
    title=label,
    attrs=@html.Attrs::build()
      .aria_label(label)
      .aria_pressed(pinned.to_string()),
    on_click=emit(InspectorDockToggled),
    @assets.decorative_icon(Pin, size=Sm),
  )
}

///|
/// On-demand floating or pinned Gate Inspector shown in Plan and Build perspectives.
fn floating_inspector(
  model : Model,
  ws : MockupWorkspace,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  guard ws.selected() is Some(item) else { @html.nothing }
  let stage = ws.stage_spec(item.stage)
  let eval = ws.evaluate_gates(item)
  let all_passed = eval.all_passed()
  let pinned = model.inspector_dock is Pinned
  @html.aside(
    class=if pinned { "mc-float-sheet pinned" } else { "mc-float-sheet" },
    attrs=@html.Attrs::build()
      .aria_label("Transition gate inspector")
      .data_set("pinned", pinned.to_string()),
    [
      @html.div(
        style=[
          "padding:0.75rem 0.875rem;border-bottom:1px solid var(--rui-border);display:flex;justify-content:space-between;align-items:flex-start;gap:0.5rem",
        ],
        [
          @html.div(style=["display:flex;flex-direction:column;gap:0.25rem"], [
            @html.div(style=["display:flex;align-items:center;gap:0.375rem"], [
              @html.span(
                class=grade_class(item.grade()),
                "Grade \{item.grade().label()} · \{item.score.value()}",
              ),
              @html.span(
                style=["font-size:0.6875rem;color:var(--rui-muted-foreground)"],
                stage.id.label(),
              ),
            ]),
            @html.strong(style=["font-size:0.875rem"], item.title),
          ]),
          @html.div(
            style=[
              "display:inline-flex;align-items:center;gap:0.2rem;flex:none",
            ],
            [
              inspector_pin_button(pinned, emit),
              @rui.button(
                variant=Ghost,
                size=IconSm,
                attrs=@html.Attrs::build().aria_label("Close gate inspector"),
                on_click=emit(CloseInspector),
                @assets.decorative_icon(Close),
              ),
            ],
          ),
        ],
      ),
      @html.div(
        style=[
          "flex:1;overflow:auto;padding:0.75rem 0.875rem;display:flex;flex-direction:column;gap:0.75rem",
        ],
        [
          @html.div(
            class="mc-surface-card",
            style=[
              "padding:0.625rem 0.75rem;font-size:0.75rem;display:flex;flex-direction:column;gap:0.25rem",
            ],
            [
              @html.div(
                "Required In: \{stage.inputs.iter().to_array().join(" · ")}",
              ),
              @html.div(
                "Expected Out: \{stage.outputs.iter().to_array().join(" · ")}",
              ),
            ],
          ),
          @html.div(style=["display:flex;flex-direction:column;gap:0.375rem"], [
            @html.span(
              class="mc-kicker",
              match eval.target {
                Some(next) => "Transition Gates -> \{next.label()}"
                None => "Terminal State"
              },
            ),
            @html.fragment(
              eval.checks
              .iter()
              .map(check => {
                @html.div(
                  class=if check.passed {
                    "mc-gate-row pass"
                  } else {
                    "mc-gate-row fail"
                  },
                  [
                    @html.strong(
                      style=[
                        "color:\{if check.passed { "var(--mc-good-fg)" } else { "var(--mc-wait-fg)" }}",
                      ],
                      if check.passed {
                        "✓"
                      } else {
                        "!"
                      },
                    ),
                    @html.div(
                      style=["display:flex;flex-direction:column;gap:0.125rem"],
                      [
                        @html.span(check.label),
                        @html.span(
                          style=[
                            "font-size:0.625rem;color:var(--rui-muted-foreground)",
                          ],
                          check.source.label(),
                        ),
                      ],
                    ),
                  ],
                )
              })
              .to_array(),
            ),
          ]),
        ],
      ),
      @html.div(
        style=[
          "padding:0.75rem 0.875rem;border-top:1px solid var(--rui-border);display:flex;flex-direction:column;gap:0.5rem",
        ],
        [
          @rui.button(
            variant=Outline,
            size=Sm,
            on_click=emit(ActionChosen(SetPerspective(Review))),
            "Open Reading & Review Packet ->",
          ),
          if !all_passed && eval.target is Some(_) {
            @rui.button(
              variant=Outline,
              size=Sm,
              on_click=emit(ResolveOpenGates(item.id)),
              "Simulate Resolving Open Gates",
            )
          } else {
            @html.nothing
          },
          @html.div(style=["display:flex;gap:0.5rem"], [
            match stage.back {
              Some(prev) =>
                @rui.button(
                  variant=Outline,
                  size=Sm,
                  style=["flex:1"],
                  on_click=emit(SendBackWorkflowItem(item.id)),
                  "<- \{prev.label()}",
                )
              None => @html.nothing
            },
            match eval.target {
              Some(next) =>
                @rui.button(
                  size=Sm,
                  style=["flex:1.4"],
                  attrs=enabled_attrs(all_passed),
                  on_click=emit(AdvanceWorkflowItem(item.id)),
                  "Advance -> \{next.label()}",
                )
              None => @html.nothing
            },
          ]),
        ],
      ),
    ],
  )
}

///|
/// On-demand floating Change & Gate Inspector sheet for live OpenSpec changes in
/// `Plan` and `Build` perspectives (live-change-navigation: UI-2).
fn live_change_inspector(
  model : Model,
  intent : @app.WorkspaceIntent,
  selected_id : String,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  guard intent.items.iter().find_first(item => item.id == selected_id)
    is Some(item) else {
    return @html.nothing
  }
  let eval = live_eval_for(model.active_live_sdlc(), item.id)
  let stage_label = live_stage_of(item.stage).label()
  let (status_text, status_color) = live_status_label(item.status)
  let grade_pill = match eval {
    Some(ev) =>
      match ev.outcome {
        Scored(score~, grade~) =>
          @html.span(
            class=live_grade_class(grade.to_string()),
            "Grade \{grade} · \{@state.format_shown_score(score)}",
          )
        Unscored => @html.span(class="mc-pill-muted", "No score")
      }
    None => @html.span(class="mc-pill-good", "Live")
  }
  let artifact_buttons : Array[@html.Html] = []
  for idx = 0; idx < item.packet.documents.length(); idx = idx + 1 {
    let doc = item.packet.documents[idx]
    let (role_mod, chip_label) = match doc.role {
      Proposal => ("role-proposal", "Intent")
      Design => ("role-design", "Arch")
      RequirementsSpecification(Proposed) => {
        let n = doc.requirements.length()
        ("role-spec", if n > 0 { "Spec · \{n}" } else { "Spec" })
      }
      RequirementsSpecification(Current) => {
        let n = doc.requirements.length()
        ("role-spec", if n > 0 { "\{n} req" } else { "Spec" })
      }
      Tasks => {
        let total = doc.tasks.length()
        if total > 0 {
          let done = doc.tasks.iter().filter(t => t.completed).count()
          (
            if done == total {
              "role-tasks-done"
            } else {
              "role-tasks"
            },
            "\{done}/\{total}",
          )
        } else {
          ("role-tasks", "Checklist")
        }
      }
      Custom(_) => ("role-custom", "Doc")
    }
    let clean_summary = doc.summary
      .trim()
      .to_owned()
      .replace_all(old="`", new="")
      .replace_all(old="**", new="")
    artifact_buttons.push(
      @html.button(
        type_="button",
        class="mc-out-item mc-packet-item \{role_mod}",
        style=["text-align:left;cursor:pointer"],
        on_click=emit(LivePacketOpened(item.id, idx)),
        [
          @html.span(class="mc-out-num \{role_mod}", "\{doc.step}"),
          @html.span(class="mc-out-body", [
            @html.span(class="mc-out-top", [
              @html.span(class="mc-cut mc-out-title", doc.title),
              @html.span(class="mc-doc-role-chip \{role_mod}", chip_label),
            ]),
            @html.span(class="mc-cut mc-out-meta-mono", doc.path),
            if !clean_summary.is_empty() {
              @html.span(class="mc-cut mc-out-meta", clean_summary)
            } else {
              @html.nothing
            },
          ]),
        ],
      ),
    )
  }
  let gates_section = match eval {
    Some(ev) => {
      let gate_rows = ev.gates
        .iter()
        .map(gate => {
          @html.div(
            class=if gate.passed {
              "mc-gate-row pass"
            } else {
              "mc-gate-row fail"
            },
            [
              @html.strong(
                style=[
                  "color:\{if gate.passed { "var(--mc-good-fg)" } else { "var(--mc-wait-fg)" }}",
                ],
                if gate.passed {
                  "✓"
                } else {
                  "!"
                },
              ),
              @html.div(
                style=[
                  "display:flex;flex-direction:column;gap:0.125rem;min-width:0",
                ],
                [
                  @html.span(gate.name),
                  @html.span(
                    style=[
                      "font-size:0.6875rem;color:var(--rui-muted-foreground);overflow-wrap:anywhere",
                    ],
                    if gate.detail.is_empty() {
                      gate.source
                    } else {
                      "\{gate.source} · \{gate.detail}"
                    },
                  ),
                ],
              ),
            ],
          )
        })
        .to_array()
      let finding_rows : Array[@html.Html] = []
      for doc_score in ev.documents {
        for f in doc_score.findings {
          if (f.severity is Warning || f.severity is Error) &&
            finding_rows.length() < 4 {
            finding_rows.push(
              @html.div(class="mc-gate-row fail", [
                @html.strong(style=["color:var(--mc-wait-fg)"], "!"),
                @html.div(
                  style=[
                    "display:flex;flex-direction:column;gap:0.125rem;min-width:0",
                  ],
                  [
                    @html.span(f.message),
                    @html.span(
                      style=[
                        "font-size:0.6875rem;font-family:var(--mc-mono);color:var(--rui-muted-foreground)",
                      ],
                      f.document_path.unwrap_or(doc_score.document_path),
                    ),
                  ],
                ),
              ]),
            )
          }
        }
      }
      @html.div(style=["display:flex;flex-direction:column;gap:0.5rem"], [
        @html.span(
          class="mc-kicker",
          match ev.next_stage {
            Some(next) => "Rego Transition Gates -> \{next}"
            None => "Rego Transition Gates"
          },
        ),
        @html.fragment(gate_rows),
        if finding_rows.is_empty() {
          @html.nothing
        } else {
          @html.div(style=["display:flex;flex-direction:column;gap:0.35rem"], [
            @html.span(class="mc-kicker", "Top Scorecard Findings"),
            @html.fragment(finding_rows),
          ])
        },
      ])
    }
    None => @html.nothing
  }
  let pinned = model.inspector_dock is Pinned
  @html.aside(
    id="mc-live-change-inspector",
    class=if pinned { "mc-float-sheet pinned" } else { "mc-float-sheet" },
    attrs=@html.Attrs::build()
      .aria_label("Change and gate inspector")
      .data_set("pinned", pinned.to_string()),
    [
      @html.div(
        style=[
          "padding:0.75rem 0.875rem;border-bottom:1px solid var(--rui-border);display:flex;justify-content:space-between;align-items:flex-start;gap:0.5rem",
        ],
        [
          @html.div(
            style=[
              "display:flex;flex-direction:column;gap:0.25rem;min-width:0;flex:1",
            ],
            [
              @html.div(
                style=[
                  "display:flex;align-items:center;gap:0.375rem;flex-wrap:wrap",
                ],
                [
                  grade_pill,
                  @html.span(
                    style=[
                      "font-size:0.6875rem;color:var(--rui-muted-foreground)",
                    ],
                    stage_label,
                  ),
                  @html.span(
                    style=[
                      "font-size:0.6875rem;font-weight:600;color:\{status_color}",
                    ],
                    status_text,
                  ),
                ],
              ),
              @html.strong(style=["font-size:0.875rem"], item.title),
              if model.open_project() is Some({ id: project, demo: false, .. }) {
                @rui.button(
                  variant=Ghost,
                  on_click=emit(
                    Improvements(Related(project, "intent:" + item.slug)),
                  ),
                  "Related feedback",
                )
              } else {
                @html.nothing
              },
              @html.span(
                style=[
                  "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--rui-muted-foreground);overflow-wrap:anywhere",
                ],
                item.slug,
              ),
            ],
          ),
          @html.div(
            style=[
              "display:inline-flex;align-items:center;gap:0.2rem;flex:none",
            ],
            [
              inspector_pin_button(pinned, emit),
              @rui.button(
                variant=Ghost,
                size=IconSm,
                attrs=@html.Attrs::build().aria_label("Close change inspector"),
                on_click=emit(CloseLiveInspector),
                @assets.decorative_icon(Close),
              ),
            ],
          ),
        ],
      ),
      @html.div(
        style=[
          "flex:1;overflow:auto;padding:0.75rem 0.875rem;display:flex;flex-direction:column;gap:0.75rem",
        ],
        [
          @html.div(
            class="mc-surface-card",
            style=[
              "padding:0.625rem 0.75rem;font-size:0.75rem;display:flex;flex-direction:column;gap:0.25rem",
            ],
            [
              @html.div(
                if item.task_progress.total > 0 {
                  "Tasks: \{item.task_progress.completed}/\{item.task_progress.total} complete"
                } else {
                  "Artifacts: \{item.packet.documents.length()} document(s)"
                },
              ),
              @html.div(
                style=[
                  "font-family:var(--mc-mono);font-size:0.6875rem;color:var(--rui-muted-foreground);overflow-wrap:anywhere",
                ],
                item.origin_path,
              ),
            ],
          ),
          @html.div(style=["display:flex;flex-direction:column;gap:0.35rem"], [
            @html.span(
              class="mc-kicker",
              "Reading Packet (\{item.packet.documents.length()})",
            ),
            if artifact_buttons.is_empty() {
              @html.p(
                style=[
                  "margin:0;font-size:0.75rem;color:var(--rui-muted-foreground)",
                ],
                "No reading-packet artifacts found for this change yet.",
              )
            } else {
              @html.div(
                style=["display:flex;flex-direction:column;gap:0.25rem"],
                artifact_buttons,
              )
            },
          ]),
          gates_section,
        ],
      ),
      @html.div(
        style=[
          "padding:0.75rem 0.875rem;border-top:1px solid var(--rui-border);display:flex;flex-direction:column;gap:0.5rem",
        ],
        [
          @rui.button(
            size=Sm,
            on_click=emit(LivePacketOpened(item.id, 0)),
            "Open Reading & Review Packet →",
          ),
        ],
      ),
    ],
  )
}

///|
/// Keep the same control while the effective title loads.
fn workflow_link(title : String, emit : @cmd.Emit[Msg]) -> @html.Html {
  @html.button(
    id=@state.workflow_trigger_id,
    class="mc-workflow-link",
    type_="button",
    attrs=@html.Attrs::build()
      .title("View workflow in Process")
      .aria_label("\{title} — View workflow in Process"),
    on_click=emit(WorkflowOpened(None)),
    [
      @assets.decorative_icon(Workflow, size=Lg),
      @html.span(title),
      @assets.decorative_icon(ChevronRight, size=Md),
    ],
  )
}
